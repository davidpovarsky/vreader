#if canImport(UIKit)
import Foundation
import PDFKit

extension PDFReaderContainerView {
    func handlePDFSelectionSettled(_ snapshot: ReadrPDFSelectionSnapshot?) {
        guard !usesPDFReadingView else { return }
        invalidatePDFSelectionMenu()
        guard !showNoteSheet, !isSavingPDFHighlight,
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
        guard !showNoteSheet, modelContainer != nil,
              let snapshot = consumePDFSelection(notification),
              let first = snapshot.events.first else { return }
        pendingSelectionEvent = first
        // Readr attaches a multi-page selection's note to its first page.
        // Save that page last so an earlier write failure retains an editable,
        // uncommitted note draft; retry does not duplicate completed pages.
        pendingNoteEvents = Array(snapshot.events.dropFirst()) + [first]
        noteText = ""
        noteSaveError = nil
        pdfViewConnection.pdfView?.clearSelection()
        showNoteSheet = true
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
