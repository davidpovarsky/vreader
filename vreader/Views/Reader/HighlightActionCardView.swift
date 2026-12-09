// Purpose: Feature #64 WI-4 — `HighlightActionCardView`, the SwiftUI
// realization of the unified highlight-action popover. ReadrAnnotationMenu
// supplies the shared create/edit strip. Metadata and excerpt live behind
// Details; the existing native card/sheet and controlled editor are retained.
//
// Presentation follows the Readr catalog; the controlled draft and all
// highlight actions retain the existing VReader contracts.
//
// Purely presentational — `mode`, `noteDraft`, and `pressedColor` all live in
// the parent (`HighlightPopoverModifier`), and user taps funnel through a
// single `(HighlightPopoverAction) -> Void`. The note editor is a *controlled*
// component (R1-6): the draft is `noteDraft` + `onDraftChange`, not a private
// `@State`, so a rapid second tap on a different highlight never shows the
// previous highlight's stale draft.
//
// @coordinates-with: HighlightActionCardSubviews.swift,
//   HighlightPopoverContent.swift, HighlightPopoverMode.swift,
//   HighlightPopoverAction.swift, HighlightPopoverModifier.swift,
//   ReaderThemeV2.swift, ReaderTypography.swift

#if canImport(UIKit)
import SwiftUI
import UIKit

/// The unified highlight-action popover view.
struct HighlightActionCardView: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    let content: HighlightPopoverContent
    let theme: ReaderThemeV2
    /// The card's interaction sub-state.
    let mode: HighlightPopoverMode
    /// `.card` (anchored, with notch) or `.sheet` (bottom) outer shell.
    let form: HighlightPopoverForm
    /// Presenter-owned note-editor draft (R1-6 — a controlled component).
    let noteDraft: String
    /// Transient press feedback on a color circle.
    let pressedColor: NamedHighlightColor?
    let onAction: (HighlightPopoverAction) -> Void
    let onDraftChange: (String) -> Void
    let onDismiss: () -> Void
    var isMutating = false
    var mutationErrorMessage: String? = nil

    @State private var showsDetails = false

    var body: some View {
        Group {
            switch form {
            case .card:
                cardContent
                    .frame(width: 320)
                    .fixedSize(horizontal: false, vertical: true)
            case .sheet:
                ScrollView {
                    cardContent
                        .frame(maxWidth: 640)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .background(palette.elevated, in: RoundedRectangle(cornerRadius: 28))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(form == .card ? "highlightPopoverCard" : "highlightPopoverSheet")
        .onChange(of: content.id) { _, _ in showsDetails = false }
    }

    // Create and edit share Readr's annotation strip. Details remain reachable
    // without turning every highlight tap into the old metadata/excerpt card.
    @ViewBuilder
    private var cardContent: some View {
        VStack(spacing: 8) {
            interactionContent.disabled(isMutating)
            if isMutating {
                ProgressView()
                    .accessibilityLabel("Updating highlight")
                    .accessibilityIdentifier("highlightPopoverMutationProgress")
                    .padding(.bottom, 8)
            }
            if let mutationErrorMessage {
                Text(mutationErrorMessage)
                    .readrSans(12, relativeTo: .caption)
                    .foregroundStyle(palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
                    .accessibilityIdentifier("highlightPopoverMutationError")
            }
        }
    }

    @ViewBuilder
    private var interactionContent: some View {
        VStack(spacing: 8) {
            switch mode {
            case .reading:
                annotationMenu
                if showsDetails { details }
            case .editing:
                HighlightPopoverMetaRow(content: content, theme: theme, onDismiss: onDismiss)
                HighlightPopoverExcerpt(content: content, theme: theme)
                editingNote
            case .confirmingDelete:
                HighlightPopoverMetaRow(content: content, theme: theme, onDismiss: onDismiss)
                HighlightPopoverExcerpt(content: content, theme: theme)
                HighlightPopoverDeleteConfirm(theme: theme, onAction: onAction)
            }
        }
    }

    private var annotationMenu: some View {
        ReadrAnnotationMenu(
            mode: .edit(currentColor: NamedHighlightColor.from(storageString: content.colorName) ?? .yellow,
                        hasNote: !content.isEmpty),
            theme: theme, colorIdentifierPrefix: "highlightPopoverColor-",
            noteIdentifier: content.isEmpty ? "highlightPopoverAddNote" : "highlightPopoverReadingNote",
            askIdentifier: "highlightPopoverAskAI", listenIdentifier: "highlightPopoverRead",
            copyIdentifier: "highlightPopoverCopy", moreIdentifier: "highlightPopoverMore",
            removeIdentifier: "highlightPopoverDelete", pressedColor: pressedColor,
            onHighlight: { onAction(.changeColor($0)) }, onNote: { onAction(.beginEdit) },
            onAsk: hasText ? { onAction(.askAI) } : nil,
            onListen: hasText ? { onAction(content.primaryListenAction) } : nil,
            onCopy: { onAction(.copy) }, onRemove: { onAction(.requestDelete) },
            additionalItems: overflowItems
        )
    }

    private var isPDFHighlight: Bool {
        content.bookFormat == .pdf
    }

    private var hasText: Bool {
        !content.highlightedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var overflowItems: [ReadrAnnotationMenuItem] {
        var items: [ReadrAnnotationMenuItem] = [
            .init(id: "highlightPopoverShare", title: "Share", systemImage: "square.and.arrow.up",
                  action: { onAction(.share) }),
            .init(id: "highlightPopoverDetails", title: showsDetails ? "Hide details" : "Highlight details",
                  systemImage: "info.circle", action: { showsDetails.toggle() })
        ]
        if isPDFHighlight && hasText {
            items.append(.init(id: "highlightPopoverReadSelectedText", title: "Read selected text",
                               systemImage: "speaker.wave.2", action: { onAction(.read) }))
        }
        if !showsDetails {
            items.append(.init(id: "highlightPopoverClose", title: "Close",
                               systemImage: "xmark", action: onDismiss))
        }
        return items
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            HighlightPopoverMetaRow(content: content, theme: theme, onDismiss: onDismiss)
            HighlightPopoverExcerpt(content: content, theme: theme)
            if !content.isEmpty {
                Text(content.note ?? "")
                    .readrSans(13, relativeTo: .callout)
                    .foregroundStyle(palette.ink)
                    .lineSpacing(4)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("highlightPopoverNotePreview")
            }
        }
    }

    private var editingNote: some View {
        VStack(alignment: .leading, spacing: 0) {
            HighlightNoteDraftEditor(
                draft: noteDraft,
                theme: theme,
                onDraftChange: onDraftChange
            )
            HStack(spacing: 4) {
                Spacer(minLength: 0)
                Button {
                    onAction(.cancelEdit)
                } label: {
                    Text("Cancel")
                        .readrSans(13, weight: .medium, relativeTo: .callout)
                        .foregroundColor(palette.muted)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("highlightPopoverEditCancel")
                Button {
                    onAction(.saveNote(noteDraft))
                } label: {
                    Text("Save")
                        .readrSans(13, weight: .semibold, relativeTo: .callout)
                        .foregroundColor(palette.paper)
                        .padding(.vertical, 6)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 8).fill(palette.ink))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("highlightPopoverEditSave")
            }
            .padding(.top, 6)
        }
        .padding(EdgeInsets(top: 0, leading: 12, bottom: 10, trailing: 12))
    }


}

/// The inline note-editor textarea — a controlled `TextEditor`. The draft is
/// owned by the presenter (`HighlightPopoverModifier`) and flows in via
/// `draft` + out via `onDraftChange`, so a rapid highlight swap or a
/// successful save never shows a stale draft (R1-6).
struct HighlightNoteDraftEditor: View {
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    let draft: String
    let theme: ReaderThemeV2
    let onDraftChange: (String) -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        TextEditor(text: Binding(
            get: { draft },
            set: { onDraftChange($0) }
        ))
        .readrSans(14, relativeTo: .body)
        .foregroundColor(palette.ink)
        .scrollContentBackground(.hidden)
        .frame(minHeight: 84, maxHeight: 132)
        .padding(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10))
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(palette.paper)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(palette.line, lineWidth: 1)
        )
        .accessibilityIdentifier("highlightPopoverNoteEditor")
        .focused($isFocused)
        .task { isFocused = true }
    }
}
#endif
