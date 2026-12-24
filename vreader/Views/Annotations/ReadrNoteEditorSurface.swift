// Readr NoteEditor card, adapted from acfa21a (MIT). Existing sheets retain
// their own drafts, validation, persistence, errors and dismissal callbacks.
import SwiftUI

private struct ReadrAnnotationThemeKey: EnvironmentKey {
    static let defaultValue: ReaderThemeV2 = .paper
}

extension EnvironmentValues {
    var readrAnnotationTheme: ReaderThemeV2 {
        get { self[ReadrAnnotationThemeKey.self] }
        set { self[ReadrAnnotationThemeKey.self] = newValue }
    }
}

struct ReadrNoteEditorSurface: View {
    let title: String
    let quotedText: String
    @Binding var text: String
    let theme: ReaderThemeV2
    let editorID: String
    let cancelID: String
    let saveID: String
    var isSaving = false
    var allowsEmptyText = false
    var isSaveEnabled = true
    var errorMessage: String? = nil
    var errorID = "readrNoteSaveError"
    let onSave: () -> Void
    let onCancel: () -> Void
    @FocusState private var isFocused: Bool

    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if !quotedText.isEmpty {
                    Text(quotedText)
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .lineLimit(3)
                        .passageAlignment(quotedText)
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) {
                            Capsule().fill(palette.line).frame(width: 3)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20)
                        .accessibilityIdentifier("\(editorID)-quote")
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(palette.danger)
                        .padding(.horizontal, 20)
                        .accessibilityIdentifier(errorID)
                }
                TextEditor(text: $text)
                    .font(.body)
                    .foregroundStyle(palette.ink)
                    .scrollContentBackground(.hidden)
                    .focused($isFocused)
                    .disabled(isSaving)
                    .accessibilityLabel(title)
                    .accessibilityIdentifier(editorID)
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Write a note")
                                .foregroundStyle(palette.faint)
                                .padding(.horizontal, 5).padding(.vertical, 8)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 15)
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(palette.elevated.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                        .disabled(isSaving)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier(cancelID)
                }
                ToolbarItem(placement: .confirmationAction) {
                    // Return belongs to the text here, so saving takes Command as well.
                    Button("Save", action: onSave)
                        .disabled(isSaving || !isSaveEnabled
                                  || (!allowsEmptyText && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                        .keyboardShortcut(.return, modifiers: .command)
                        .accessibilityIdentifier(saveID)
                }
            }
        }
        .tint(palette.ink)
        .readrReaderScheme(theme)
        .presentationBackground(palette.elevated)
        .task { isFocused = true }
    }
}
