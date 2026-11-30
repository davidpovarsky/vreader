// Library presentation adapter for the existing annotation editors. The
// in-reader Edit notification route and all persistence APIs are unchanged.
import SwiftUI
import SwiftData

struct ReadrLibraryAnnotationEditor: View {
    let item: AnnotationStreamItem
    let modelContainer: ModelContainer
    let theme: ReaderThemeV2

    var body: some View {
        switch item {
        case .standalone(let record):
            AnnotationEditSheet(initialContent: record.content, onSave: { _ in }, onSaveAsync: { draft in
                let persistence = PersistenceActor(modelContainer: modelContainer)
                try await persistence.updateAnnotation(annotationId: record.annotationId, content: draft)
            })
            .environment(\.readrAnnotationTheme, theme)
        case .highlight(let record):
            ReadrLibraryHighlightEditor(record: record, modelContainer: modelContainer, theme: theme)
        }
    }
}

private struct ReadrLibraryHighlightEditor: View {
    let record: HighlightRecord
    let modelContainer: ModelContainer
    let theme: ReaderThemeV2
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String
    @State private var isSaving = false
    @State private var saveError: String?

    init(record: HighlightRecord, modelContainer: ModelContainer, theme: ReaderThemeV2) {
        self.record = record
        self.modelContainer = modelContainer
        self.theme = theme
        _draft = State(initialValue: record.note ?? "")
    }

    var body: some View {
        HighlightActionCardView(
            content: HighlightPopoverPresenter.content(for: record, sourceRect: .zero, chapter: nil),
            theme: theme, mode: .editing, form: .sheet,
            noteDraft: draft, pressedColor: nil,
            onAction: { action in
                switch action {
                case .saveNote(let value): save(value)
                case .cancelEdit: dismiss()
                default: break // Color/copy/share/delete controls are not rendered in editing mode.
                }
            },
            onDraftChange: { draft = $0 },
            onDismiss: { dismiss() }
        )
        .disabled(isSaving)
        .interactiveDismissDisabled(isSaving)
        .overlay { if isSaving { ProgressView().accessibilityLabel("Saving note") } }
        .presentationDetents([.medium, .large])
        .alert("Couldn’t save note", isPresented: .init(
            get: { saveError != nil }, set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
    }

    private func save(_ value: String) {
        guard !isSaving else { return }
        isSaving = true
        Task { @MainActor in
            do {
                let persistence = PersistenceActor(modelContainer: modelContainer)
                try await persistence.updateHighlightNote(
                    highlightId: record.highlightId,
                    note: HighlightCoordinator.normalizedNote(value)
                )
                isSaving = false
                dismiss()
            } catch {
                isSaving = false
                saveError = "Your draft is still here. Please try saving again."
            }
        }
    }
}
