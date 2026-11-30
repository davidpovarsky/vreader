// Per-page PDF annotation persistence through the existing coordinator.
// The original PDF is never rewritten. Note drafts survive a failed save.
#if canImport(UIKit)
import SwiftUI
import SwiftData

extension PDFReaderContainerView {
    /// Kept as the one-page entry point used by the existing debug harness.
    func handleHighlightAction(
        event: ReaderSelectionEvent, container: ModelContainer, color: String = "yellow"
    ) {
        savePDFHighlightEvents([event], container: container, color: color)
        pendingSelectionEvent = nil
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
            renderer: highlightRenderer, persistence: PersistenceActor(modelContainer: container),
            bookFingerprintKey: viewModel.bookFingerprintKey
        )
        highlightCoordinator = coordinator
        return coordinator
    }

    @ViewBuilder
    var pdfNoteInputSheet: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if let event = pendingSelectionEvent {
                    Text(event.selectedText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal)
                }
                TextEditor(text: $noteText)
                    .frame(minHeight: 100)
                    .padding(.horizontal)
                    .disabled(isSavingPDFNote)
                    .accessibilityIdentifier("pdfNoteTextEditor")
                if let noteSaveError {
                    Text(noteSaveError)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .padding(.horizontal)
                        .accessibilityIdentifier("pdfNoteSaveError")
                }
                Spacer()
            }
            .padding(.top)
            .navigationTitle("Add Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { showNoteSheet = false }
                        .disabled(isSavingPDFNote)
                        .accessibilityIdentifier("pdfNoteCancelButton")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { savePDFNoteDraft() }
                        .disabled(isSavingPDFNote || pendingNoteEvents.isEmpty)
                        .accessibilityIdentifier("pdfNoteSaveButton")
                }
            }
        }
        .interactiveDismissDisabled(isSavingPDFNote)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    func savePDFNoteDraft() {
        guard !isSavingPDFNote, let container = modelContainer,
              let event = pendingSelectionEvent,
              case .pdf(let notePage, _) = event.anchor,
              !pendingNoteEvents.isEmpty else { return }
        isSavingPDFNote = true
        noteSaveError = nil
        let events = pendingNoteEvents
        let draft = HighlightCoordinator.normalizedNote(noteText)
        let coordinator = pdfHighlightCoordinator(container: container)
        let fingerprint = viewModel.bookFingerprint
        let totalPages = viewModel.totalPages
        Task {
            let remaining = await ReadrPDFHighlightWriter.save(
                events: events, fingerprint: fingerprint, totalPages: totalPages,
                notePage: notePage, note: draft
            ) { locator, event, note in
                await coordinator.create(locator: locator, anchor: event.anchor,
                    selectedText: event.selectedText, color: "yellow", note: note) != nil
            }
            pendingNoteEvents = remaining
            isSavingPDFNote = false
            if remaining.isEmpty {
                showNoteSheet = false
            } else {
                noteSaveError = "The note hasn't been saved. Your draft is kept; try Save again to finish the remaining pages."
            }
        }
    }

    func clearPDFNoteDraft() {
        pendingSelectionEvent = nil
        pendingNoteEvents = []
        noteText = ""
        noteSaveError = nil
    }
}
#endif
