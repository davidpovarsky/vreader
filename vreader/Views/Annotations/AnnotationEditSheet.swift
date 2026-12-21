// Purpose: Sheet for editing annotation content.
// Provides TextEditor with Save/Cancel actions.
//
// The library-wide Readr Notes adapter reuses this editor with awaited saves.
// Existing synchronous callers retain their original callback/dismiss behavior.

import SwiftUI

/// Sheet for editing an annotation's content.
struct AnnotationEditSheet: View {
    let initialContent: String
    let onSave: (String) -> Void
    /// Optional library-review adapter. Existing synchronous callers retain
    /// their behavior; async saves keep this editor/draft open until success.
    var onSaveAsync: ((String) async throws -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.readrAnnotationTheme) private var theme
    @State private var content: String = ""
    @State private var isSaving = false
    @State private var saveError: String?

    init(initialContent: String, onSave: @escaping (String) -> Void,
         onSaveAsync: ((String) async throws -> Void)? = nil) {
        self.initialContent = initialContent
        self.onSave = onSave
        self.onSaveAsync = onSaveAsync
        _content = State(initialValue: initialContent)
    }

    var body: some View {
        ReadrNoteEditorSurface(title: String(localized: "Edit Annotation"), quotedText: "", text: $content,
            theme: theme, editorID: "annotationEditContent", cancelID: "annotationEditCancel",
            saveID: "annotationEditSave", isSaving: isSaving,
            onSave: save, onCancel: { dismiss() })
        .interactiveDismissDisabled(isSaving)
        .overlay { if isSaving { ProgressView().accessibilityLabel("Saving annotation") } }
        .alert("Couldn’t save annotation", isPresented: .init(
            get: { saveError != nil }, set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: {
            Text(saveError ?? "")
        }
    }

    private func save() {
        guard !isSaving else { return }
        guard let onSaveAsync else {
            onSave(content)
            dismiss()
            return
        }
        let draft = content
        isSaving = true
        Task { @MainActor in
            do {
                try await onSaveAsync(draft)
                isSaving = false
                dismiss()
            } catch {
                isSaving = false
                saveError = String(localized: "Your draft is still here. Please try saving again.")
            }
        }
    }
}
