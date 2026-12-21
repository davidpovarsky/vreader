// Purpose: Sheet for adding a new annotation note with multi-line text input.
// Shows the selected text as context and provides a TextEditor for the note.
//
// @coordinates-with: TXTReaderContainerView.swift, MDReaderContainerView.swift

import SwiftUI

/// Sheet for creating an annotation with a multi-line text editor (bug #49).
struct AddNoteSheet: View {
    let selectedText: String
    @Binding var noteText: String
    let onSave: () -> Void
    let onCancel: () -> Void
    var isSaving = false
    var errorMessage: String? = nil
    /// Legacy callers capture synchronously before dismissal. Safe async
    /// sessions own both closes so a stale callback cannot dismiss a newer sheet.
    var dismissAfterActions = true

    @Environment(\.dismiss) private var dismiss
    @Environment(\.readrAnnotationTheme) private var theme

    var body: some View {
        ReadrNoteEditorSurface(title: String(localized: "Add Note"), quotedText: String(selectedText.prefix(200)),
            text: $noteText, theme: theme, editorID: "addNoteTextEditor",
            cancelID: "addNoteCancel", saveID: "addNoteSave",
            isSaving: isSaving, errorMessage: errorMessage, errorID: "addNoteSaveError",
            onSave: { onSave(); if dismissAfterActions { dismiss() } },
            onCancel: { onCancel(); if dismissAfterActions { dismiss() } })
            .interactiveDismissDisabled(isSaving)
    }
}
