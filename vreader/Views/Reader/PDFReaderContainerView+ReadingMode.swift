#if canImport(UIKit)
import SwiftUI
import PDFKit

struct PDFLocationNotice: Identifiable {
    let id = UUID()
    let page: Int
    var message: String { String(localized: "Page \(page + 1). Exact position unavailable.") }
}

extension PDFReaderContainerView {
    private var prefersPDFReadingView: Bool {
        ReadrPDFReadingMode(rawValue: pdfReadingModeRaw) == .readingView
    }

    var usesPDFReadingView: Bool {
        prefersPDFReadingView && pdfViewConnection.capabilities.canReadText
            && viewModel.isDocumentLoaded && didRestorePDFPosition
    }

    var reportsNativePDFPageChanges: Bool {
        let capabilities = pdfViewConnection.capabilities
        // A new PDFView starts at page one while its document is attaching.
        return didRestorePDFPosition && viewModel.isDocumentLoaded
            && capabilities.isAvailable && !capabilities.isLocked
            && (!prefersPDFReadingView || !capabilities.canReadText)
            && !pdfReadingSession.isActive && nativeModeReturnRequest == nil
    }

    var readingModeContent: some View {
        navigationContent
            .onChange(of: pdfReadingModeRaw) { _, _ in updatePDFReadingMode() }
            .onChange(of: pdfViewConnection.generation) { _, _ in
                let documentChanged = pdfReadingSession.source?.documentIdentity != pdfViewConnection.documentIdentity
                updatePDFReadingMode(allowResume: !pdfReadingSession.isActive || documentChanged)
                ensureBilingualViewModel()
            }
            .onChange(of: settingsStore?.epubLayout) { _, _ in invalidatePDFReadingSelection() }
            .onChange(of: settingsStore?.prefersFacingPages) { _, _ in invalidatePDFReadingSelection() }
            .onChange(of: settingsStore?.typography) { _, _ in invalidatePDFReadingSelection() }
            .onReceive(NotificationCenter.default.publisher(for: .searchHighlightClear)) { _ in
                pdfNativeNavigation.clear()
                pdfReadingSession.clearTemporaryHighlight()
            }
    }

    @ViewBuilder
    var readingViewSurface: some View {
        if let source = pdfReadingSession.source {
            ReadrPDFReadingView(session: pdfReadingSession, source: source,
                connection: pdfViewConnection, settingsStore: settingsStore,
                records: pdfAnnotationMirror.records, readerToken: readerToken,
                onTurn: { turnPDFReadingPage(forward: $0) },
                onSelection: handlePDFReadingSelection,
                onShowOriginal: { pdfReadingModeRaw = ReadrPDFReadingMode.originalPages.rawValue })
                .id(source.id)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    // Its room stays reserved, so hiding it cannot reflow the text.
                    if (showsPDFProgress || interfaceKit == .yuedu) && (ttsService?.state ?? .idle) == .idle {
                        progressOverlay
                            .opacity(isChromeVisible ? 1 : 0)
                            .allowsHitTesting(isChromeVisible)
                            .accessibilityHidden(!isChromeVisible)
                    }
                }
        }
    }

    func updatePDFReadingMode(allowResume: Bool = false) {
        guard didRestorePDFPosition, viewModel.isDocumentLoaded else { return }
        invalidatePDFReadingSelection()
        pdfNativeNavigation.clear()
        // Keep the canonical reading session while PDFKit replaces its view.
        let capabilities = pdfViewConnection.capabilities
        guard capabilities.isAvailable, !capabilities.isLocked else { return }
        if usesPDFReadingView {
            nativeModeReturnRequest = nil
            restoredPage = nil
            _ = pdfReadingSession.activate(connection: pdfViewConnection,
                fingerprint: viewModel.bookFingerprintKey, pageIndex: viewModel.currentPageIndex,
                allowResume: allowResume)
        } else if pdfReadingSession.isActive {
            let canonicalPage = pdfReadingSession.source?.pageIndex ?? viewModel.currentPageIndex
            // Suppress transitional PDFKit page notifications before the
            // reading session moves the underlying native viewport.
            if let identity = pdfViewConnection.documentIdentity {
                nativeModeReturnRequest = ReadrPDFModeReturnRequest(
                    documentIdentity: identity, pageIndex: canonicalPage)
            }
            pdfReadingSession.deactivate()
            restoredPage = nil
            // Do not adopt a neighbouring page while the toolbar/window
            // layout is still changing. The bridge reports the actual page.
            if !pdfViewConnection.capabilities.canReadText {
                nativeModeReturnRequest = nil
                pdfReadingSession.invalidate()
            }
        } else if !pdfViewConnection.capabilities.canReadText {
            nativeModeReturnRequest = nil
            pdfReadingSession.invalidate()
        }
    }

    func finishNativeModeReturn(_ requestID: UUID, _ page: Int) {
        guard nativeModeReturnRequest?.id == requestID, !usesPDFReadingView else { return }
        nativeModeReturnRequest = nil
        viewModel.pageDidChange(to: page)
    }

    func invalidatePDFReadingSelection() {
        invalidatePDFSelectionMenu()
        pdfSelectionRevision &+= 1
        pdfViewConnection.pdfView?.clearSelection()
    }

    func turnPDFReadingPage(forward: Bool) {
        guard usesPDFReadingView else { return }
        invalidatePDFReadingSelection()
        if pdfReadingSession.turn(forward: forward, layout: settingsStore?.epubLayout ?? .scroll),
           let page = pdfReadingSession.source?.pageIndex {
            viewModel.pageDidChange(to: page)
        }
    }

    func handlePDFReadingSelection(_ info: TextSelectionInfo, token: UUID, source: ReadrPDFPageSource) {
        guard usesPDFReadingView, source.id == pdfReadingSession.source?.id,
              pdfNoteDraft == nil, !isSavingPDFHighlight,
              let capture = ReadrPDFReflowSelection.capture(info, source: source, connection: pdfViewConnection) else { return }
        invalidatePDFSelectionMenu()
        _ = selectionTokenCache.store(capture.snapshot, token: token)
        SelectionPopoverRequest.post(payload: capture.request(token: token, readerToken: readerToken))
    }

    func navigatePDF(_ notification: Notification) {
        guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken),
              let locator = notification.object as? Locator,
              locator.bookFingerprint.canonicalKey == viewModel.bookFingerprintKey,
              let page = locator.page, page >= 0, page < viewModel.totalPages,
              let view = pdfViewConnection.pdfView, let document = view.document else { return }
        nativeModeReturnRequest = nil
        invalidatePDFReadingSelection()
        restoredPage = nil
        searchHighlightText = nil // The legacy first-quote bridge path is never used by this host.
        var exact = false
        var attemptedExact = false
        if let target = ReadrPDFNavigationRequest.destinationTarget(from: notification) {
            attemptedExact = true
            if target.pageIndex == page {
                exact = usesPDFReadingView ? pdfReadingSession.navigate(to: target)
                    : pdfNativeNavigation.navigate(to: target, connection: pdfViewConnection)
            }
        } else if let target = ReadrPDFNavigationRequest.textTarget(from: notification) {
            attemptedExact = true
            if target.pageIndex == page { exact = navigatePDFText(target) }
        } else if let annotation = ReadrPDFNavigationRequest.annotationTarget(from: notification) {
            attemptedExact = true
            if annotation.pageIndex == page,
               let target = ReadrPDFAnnotationNavigation.textTarget(for: annotation,
                    fingerprint: viewModel.bookFingerprintKey, connection: pdfViewConnection) {
                exact = navigatePDFText(target)
            }
        } else if let quote = locator.textQuote, !quote.isEmpty {
            attemptedExact = true
            if let source = ReadrPDFPageSource.capture(pageIndex: page, connection: pdfViewConnection),
               let range = ReadrPDFQuoteResolver.uniqueRange(of: quote, in: source.text,
                   before: locator.textContextBefore, after: locator.textContextAfter),
               let target = source.target(for: range) { exact = navigatePDFText(target) }
        }
        if !exact {
            pdfNativeNavigation.clear()
            if usesPDFReadingView { _ = pdfReadingSession.moveToPage(page, offsetUTF16: 0) }
            else if let nativePage = document.page(at: page) { view.openPage(nativePage) }
            pdfReadingSession.setStatus(nil)
        } else if !usesPDFReadingView { pdfReadingSession.setStatus(nil) }
        // Keep navigation feedback separate from persistent permission or
        // bilingual errors. A second request, even to the same page, replaces it.
        pdfLocationNotice = attemptedExact && !exact ? PDFLocationNotice(page: page) : nil
        viewModel.pageDidChange(to: page)
    }

    private func navigatePDFText(_ target: ReadrPDFTextTarget) -> Bool {
        usesPDFReadingView ? pdfReadingSession.navigate(to: target)
            : pdfNativeNavigation.navigate(to: target, connection: pdfViewConnection)
    }
}
#endif
