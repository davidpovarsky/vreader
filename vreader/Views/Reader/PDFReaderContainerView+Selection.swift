#if canImport(UIKit)
import Foundation
import PDFKit

extension PDFReaderContainerView {
    func handlePDFSelectionSettled(_ snapshot: ReadrPDFSelectionSnapshot?) {
        guard !usesPDFReadingView else { return }
        invalidatePDFSelectionMenu()
        guard pdfNoteDraft == nil, !isSavingPDFHighlight,
              let snapshot, snapshot.belongs(to: pdfViewConnection.pdfView?.document) else { return }
        let token = selectionTokenCache.store(snapshot)
        var payload = SelectionPopoverRequestPayload.tokenBacked(
            text: snapshot.selectedText, requestToken: token, readerToken: readerToken)
        let pages = viewModel.totalPages
        let locations = snapshot.events.compactMap { event -> ReaderSharedPassage.Location? in
            guard case let .pdf(page, rects) = event.anchor, !rects.isEmpty,
                  page >= 0, page < pages,
                  let locator = LocatorFactory.pdf(fingerprint: viewModel.bookFingerprint, page: page,
                      totalProgression: Double(page) / Double(max(pages - 1, 1)),
                      textQuote: event.selectedText) else { return nil }
            return .init(locator: locator, anchor: event.anchor)
        }
        if locations.count == snapshot.events.count { payload.shareLocations = locations }
        SelectionPopoverRequest.post(payload: payload)
    }

    func invalidatePDFSelectionMenu() {
        let token = selectionTokenCache.token
        selectionTokenCache.clear()
        if let token { SelectionPopoverRequest.dismiss(requestToken: token) }
    }

    func handlePDFHighlightRequest(_ notification: Notification) {
        guard !isSavingPDFHighlight, let container = modelContainer,
              let snapshot = consumePDFSelection(notification) else { return }
        let color = (notification.userInfo?["color"] as? String)
            .flatMap(NamedHighlightColor.init(rawValue:))?.rawValue ?? "yellow"
        // The captured native copy owns the geometry. Clearing the on-screen
        // handles after the action cannot change any page's saved range.
        pdfViewConnection.pdfView?.clearSelection()
        savePDFHighlightEvents(snapshot.events, container: container, color: color)
    }

    func handlePDFNoteRequest(_ notification: Notification) {
        guard pdfNoteDraft == nil, modelContainer != nil,
              let snapshot = consumePDFSelection(notification),
              let draft = ReadrPDFNoteDraft(events: snapshot.events) else { return }
        pdfViewConnection.pdfView?.clearSelection()
        pdfNoteDraft = draft
    }


    /// The menu's exact native identity is resolved before narration preparation.
    /// Saved annotations use the existing complete-quote/geometry validator.
    func handlePDFListenFromHereRequest(_ notification: Notification) {
        guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken),
              let selection = notification.object as? TextSelectionInfo else { return }
        var target: ReadrPDFTextTarget?
        if pdfViewConnection.capabilities.canSelectText {
            if notification.userInfo?["highlightID"] != nil {
                if let id = notification.userInfo?["highlightID"] as? UUID,
                   let record = pdfAnnotationMirror.records.first(where: { $0.highlightId == id }),
                   record.locator.bookFingerprint.canonicalKey == viewModel.bookFingerprintKey,
                   record.selectedText.utf16.elementsEqual(selection.selectedText.utf16),
                   let anchor = record.anchor,
                   let requestedAnchor = notification.userInfo?["highlightAnchor"] as? AnnotationAnchor,
                   anchor == requestedAnchor,
                   let page = record.locator.page {
                    target = ReadrPDFAnnotationNavigation.textTarget(for: .init(
                        bookFingerprintKey: viewModel.bookFingerprintKey, pageIndex: page,
                        anchor: anchor, expectedText: record.selectedText),
                        fingerprint: viewModel.bookFingerprintKey, connection: pdfViewConnection)
                }
            } else {
                target = selectionTokenCache.consume(
                    token: notification.userInfo?["selectionRequestToken"] as? UUID,
                    document: pdfViewConnection.pdfView?.document)?.narrationTarget(in: pdfViewConnection)
            }
        }
        var info: [AnyHashable: Any] = ["fingerprintKey": viewModel.bookFingerprintKey]
        if let identity = pdfViewConnection.documentIdentity { info["pdfDocumentIdentity"] = identity }
        NotificationCenter.default.post(name: .readerPDFListenFromHereResolved, object: target,
            userInfo: ReadrReaderEventTarget.userInfo(readerToken: readerToken, merging: info))
    }

    private func consumePDFSelection(_ notification: Notification) -> ReadrPDFSelectionSnapshot? {
        guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken) else { return nil }
        guard pdfViewConnection.capabilities.canCreateAnnotations else {
            pdfReadingSession.setStatus("This PDF does not permit annotations.")
            invalidatePDFSelectionMenu()
            return nil
        }
        guard let snapshot = selectionTokenCache.consume(
            token: notification.userInfo?["selectionRequestToken"] as? UUID,
            document: pdfViewConnection.pdfView?.document
        ) else { return nil }
        guard !snapshot.events.isEmpty else {
            pdfReadingSession.setStatus("This selection cannot be saved across all selected pages.")
            return nil
        }
        return snapshot
    }
}
#endif
