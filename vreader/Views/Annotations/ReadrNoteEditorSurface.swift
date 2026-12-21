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
    @ScaledMetric(relativeTo: .body) private var minimumEditorHeight: CGFloat = 88
    @ScaledMetric(relativeTo: .body) private var maximumEditorHeight: CGFloat = 160
    @Environment(\.dynamicTypeSize) private var typeSize

    private var palette: ReadrPalette { ReadrPalette(theme: theme) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("NOTE")
                    .readrSans(10, weight: .semibold, relativeTo: .caption)
                    .tracking(1.4)
                    .foregroundStyle(palette.faint)
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isHeader)
                if !quotedText.isEmpty {
                    Text("“\(quotedText)”")
                        .readrSerif(12, relativeTo: .subheadline)
                        .italic()
                        .foregroundStyle(palette.muted)
                        .lineSpacing(3)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                        .padding(.leading, 10)
                        .overlay(alignment: .leading) { palette.muted.frame(width: 2) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "“\(quotedText)”"))
                        .accessibilityAddTraits(.isStaticText)
                        .accessibilityIdentifier("\(editorID)-quote")
                }
                TextEditor(text: $text)
                    .readrSans(12.5, relativeTo: .body)
                    .foregroundStyle(palette.ink)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: minimumEditorHeight, maxHeight: maximumEditorHeight)
                    .background(palette.paper, in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(palette.line, lineWidth: 1))
                    .disabled(isSaving)
                    .accessibilityIdentifier(editorID)
                if let errorMessage {
                    Text(errorMessage)
                        .readrSans(12, relativeTo: .callout)
                        .foregroundStyle(palette.danger)
                        .accessibilityIdentifier(errorID)
                }
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button(action: onCancel) {
                        Text("Cancel")
                            .readrSans(12, relativeTo: .callout)
                            .foregroundStyle(palette.muted)
                            .padding(.horizontal, 8)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .disabled(isSaving)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier(cancelID)
                    Button(action: onSave) {
                        Text("Save")
                            .readrSans(12, weight: .semibold, relativeTo: .callout)
                            .foregroundStyle(palette.paper)
                            .padding(.horizontal, 14)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(palette.ink, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(isSaving || !isSaveEnabled
                              || (!allowsEmptyText && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier(saveID)
                }
                .buttonStyle(.plain)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(palette.elevated)
        .readrReaderScheme(theme)
        .presentationBackground(palette.elevated)
    }
}
