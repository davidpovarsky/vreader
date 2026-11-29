// Purpose: Sheet for editing annotation content.
// Provides TextEditor with Save/Cancel actions.
//
// Note: feature #62 deleted the legacy `AnnotationListView` (its only
// former caller). This sheet is retained un-wired — out of scope for
// #62; a future note-edit affordance can adopt it.

import SwiftUI

/// Sheet for editing an annotation's content.
struct AnnotationEditSheet: View {
    let initialContent: String
    let onSave: (String) -> Void
    /// Optional library-review adapter. Existing synchronous callers retain
    /// their behavior; async saves keep this editor/draft open until success.
    var onSaveAsync: ((String) async throws -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var content: String = ""
    @State private var isSaving = false
    @State private var saveError: String?

    var body: some View {
        NavigationStack {
            TextEditor(text: $content)
                .accessibilityIdentifier("annotationEditContent")
                .disabled(isSaving)
                .scrollContentBackground(.hidden)
                .readrSans(16)
                .padding()
                .modifier(ReadrFormStyle())
                .navigationTitle("Edit Annotation")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            dismiss()
                        }
                        .disabled(isSaving)
                        .accessibilityIdentifier("annotationEditCancel")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            save()
                        }
                        .disabled(isSaving || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("annotationEditSave")
                    }
                }
        }
        .onAppear {
            content = initialContent
        }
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
                saveError = "Your draft is still here. Please try saving again."
            }
        }
    }
}
