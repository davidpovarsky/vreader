// Per-page PDF annotation persistence through the existing coordinator.
// The original PDF is never rewritten. Note drafts survive a failed save.
#if canImport(UIKit)
import SwiftUI
import SwiftData
import Observation

extension PDFReaderContainerView {
    /// Kept as the one-page entry point used by the existing debug harness.
    func handleHighlightAction(
        event: ReaderSelectionEvent, container: ModelContainer, color: String = "yellow"
    ) {
        savePDFHighlightEvents([event], container: container, color: color)
    }

    func savePDFHighlightEvents(
        _ events: [ReaderSelectionEvent], container: ModelContainer, color: String
    ) {
        guard !isSavingPDFHighlight, !events.isEmpty else { return }
        isSavingPDFHighlight = true
        let coordinator = pdfHighlightCoordinator(container: container)
        let fingerprint = viewModel.bookFingerprint
        let totalPages = viewModel.totalPages
        Task {
            let remaining = await ReadrPDFHighlightWriter.save(
                events: events, fingerprint: fingerprint, totalPages: totalPages
            ) { locator, event, _ in
                await coordinator.create(locator: locator, anchor: event.anchor,
                    selectedText: event.selectedText, color: color) != nil
            }
            failedHighlightEvents = remaining
            failedHighlightColor = color
            isSavingPDFHighlight = false
            showHighlightSaveError = !remaining.isEmpty
        }
    }

    /// The live renderer is already bound by the bridge. Creating the same
    /// coordinator lazily avoids the old pre-coordinator fallback painting an
    /// annotation before its persistence succeeded (or losing a second page).
    private func pdfHighlightCoordinator(container: ModelContainer) -> HighlightCoordinator {
        if let highlightCoordinator { return highlightCoordinator }
        let coordinator = HighlightCoordinator(
            renderer: ReadrPDFMirroredHighlightRenderer(native: highlightRenderer, mirror: pdfAnnotationMirror),
            persistence: PersistenceActor(modelContainer: container),
            bookFingerprintKey: viewModel.bookFingerprintKey
        )
        highlightCoordinator = coordinator
        return coordinator
    }

    func pdfNoteInputSheet(_ draft: ReadrPDFNoteDraft) -> some View {
        @Bindable var draft = draft
        return ReadrNoteEditorSurface(title: String(localized: "Add Note"), quotedText: draft.selectedText,
            text: $draft.text, theme: settingsStore?.theme ?? .paper,
            editorID: "pdfNoteTextEditor", cancelID: "pdfNoteCancelButton", saveID: "pdfNoteSaveButton",
            isSaving: draft.isSaving, allowsEmptyText: true, isSaveEnabled: !draft.pendingEvents.isEmpty,
            errorMessage: draft.errorMessage, errorID: "pdfNoteSaveError",
            onSave: { savePDFNoteDraft(draft) }, onCancel: { dismissPDFNoteDraft(draft) })
            .interactiveDismissDisabled(draft.isSaving)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
    }

    private func savePDFNoteDraft(_ draft: ReadrPDFNoteDraft) {
        guard pdfNoteDraft?.id == draft.id, !draft.isSaving,
              let container = modelContainer, !draft.pendingEvents.isEmpty else { return }
        draft.isSaving = true
        draft.errorMessage = nil
        let events = draft.pendingEvents
        let noteText = HighlightCoordinator.normalizedNote(draft.text)
        let coordinator = pdfHighlightCoordinator(container: container)
        let fingerprint = viewModel.bookFingerprint
        let totalPages = viewModel.totalPages
        Task {
            let remaining = await ReadrPDFHighlightWriter.save(
                events: events, fingerprint: fingerprint, totalPages: totalPages,
                notePage: draft.firstPage, note: noteText
            ) { locator, event, note in
                await coordinator.create(locator: locator, anchor: event.anchor,
                    selectedText: event.selectedText, color: "yellow", note: note) != nil
            }
            draft.pendingEvents = remaining
            draft.isSaving = false
            if remaining.isEmpty {
                dismissPDFNoteDraft(draft)
            } else {
                draft.errorMessage = String(localized: "The note hasn't been saved. Your draft is kept; try Save again to finish the remaining pages.")
            }
        }
    }

    private func dismissPDFNoteDraft(_ draft: ReadrPDFNoteDraft) {
        if pdfNoteDraft?.id == draft.id {
            pdfNoteDraft = nil
        }
    }
}

/// The sheet retains its captured selection independently of reader or popover updates.
@Observable @MainActor
final class ReadrPDFNoteDraft: Identifiable {
    let id = UUID()
    let selectedText: String
    let firstPage: Int
    var pendingEvents: [ReaderSelectionEvent]
    var text = ""
    var isSaving = false
    var errorMessage: String?

    init?(events: [ReaderSelectionEvent]) {
        guard let first = events.first, case .pdf(let page, _) = first.anchor else { return nil }
        selectedText = first.selectedText
        firstPage = page
        // Write the selected note's page last. A retry only contains unfinished pages.
        pendingEvents = Array(events.dropFirst()) + [first]
    }
}
#endif
