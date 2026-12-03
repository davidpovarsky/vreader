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
        SelectionPopoverRequest.postTokenBacked(text: snapshot.selectedText, requestToken: token, readerToken: readerToken)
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

    private func consumePDFSelection(_ notification: Notification) -> ReadrPDFSelectionSnapshot? {
        guard ReadrReaderEventTarget.accepts(notification, readerToken: readerToken) else { return nil }
        guard pdfViewConnection.capabilities.canCreateAnnotations else {
            pdfReadingSession.setStatus("This PDF does not permit annotations.")
            invalidatePDFSelectionMenu()
            return nil
        }
        return selectionTokenCache.consume(
            token: notification.userInfo?["selectionRequestToken"] as? UUID,
            document: pdfViewConnection.pdfView?.document
        )
    }
}
#endif
