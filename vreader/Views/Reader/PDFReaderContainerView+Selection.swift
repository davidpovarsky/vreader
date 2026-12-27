#if canImport(UIKit)
import Foundation
import PDFKit

extension PDFReaderContainerView {
    func handlePDFSelectionSettled(_ snapshot: ReadrPDFSelectionSnapshot?) {
        guard !usesPDFReadingView else { return }
        invalidatePDFSelectionMenu()
        guard pdfNoteDraft == nil, !isSavingPDFHighlight,
              let snapshot, snapshot.belongs(to: pdfViewConnection.pdfView?.document) else { return }
        let finish = AsufaSignals.begin(.pdfToolbar)
        let token = selectionTokenCache.store(snapshot)
        SelectionPopoverRequest.postTokenBacked(text: snapshot.selectedText, requestToken: token, readerToken: readerToken)
        finish(.success)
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
        let saved = (notification.userInfo?["highlightID"] as? UUID).flatMap { id in
            pdfAnnotationMirror.records.first { $0.highlightId == id }?.locator.page
        }
        let document = pdfViewConnection.pdfView?.document
        let snapshot = selectionTokenCache.consume(token: notification.userInfo?["selectionRequestToken"] as? UUID,
            document: document)
        let first = document.flatMap { pdf in snapshot?.nativeSelection.pages.map { pdf.index(for: $0) }.min() }
        let index = saved ?? first ?? viewModel.currentPageIndex
        pdfActionPreparation.run(index: index, connection: pdfViewConnection) { _ in
            finishPDFListen(notification, selection: selection, snapshot: snapshot)
        }
    }

    private func finishPDFListen(_ notification: Notification, selection: TextSelectionInfo,
                                 snapshot: ReadrPDFSelectionSnapshot?) {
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
                target = snapshot?.narrationTarget(in: pdfViewConnection)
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
            pdfReadingSession.setStatus(String(localized: "This PDF does not permit annotations."))
            invalidatePDFSelectionMenu()
            return nil
        }
        guard let snapshot = selectionTokenCache.consume(
            token: notification.userInfo?["selectionRequestToken"] as? UUID,
            document: pdfViewConnection.pdfView?.document
        ) else { return nil }
        guard !snapshot.events.isEmpty else {
            pdfReadingSession.setStatus(String(localized: "This selection cannot be saved across all selected pages."))
            return nil
        }
        return snapshot
    }
}
#endif
