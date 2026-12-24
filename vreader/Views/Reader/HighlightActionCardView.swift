// Purpose: Feature #64 WI-4 — `HighlightActionCardView`, the SwiftUI
// realization of the unified highlight-action popover. ReadrAnnotationMenu
// supplies the shared create/edit strip. Metadata and excerpt live behind
// Details; the existing native card/sheet and controlled editor are retained.
//
// Presentation follows the Readr catalog; the controlled draft and all
// highlight actions retain the existing VReader contracts.
//
// The router owns mode, pressed color and the live note draft. User taps
// funnel through one action callback. The generation-scoped draft binding
// keeps the editor on the current highlight through successive input events.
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
    @Binding var noteDraft: String
    /// Transient press feedback on a color circle.
    let pressedColor: NamedHighlightColor?
    let onAction: (HighlightPopoverAction) -> Void
    let onDismiss: () -> Void
    var isMutating = false
    var mutationErrorMessage: String? = nil

    @State private var showsDetails = false

    /// The height the menu needs, so the sheet that holds it can be exactly that tall.
    var onMenuHeight: (CGFloat) -> Void = { _ in }

    var body: some View {
        Group {
            if mode == .editing {
                editor
            } else {
                switch form {
                case .card:
                    menuContent.frame(width: 340)
                case .sheet:
                    ScrollView {
                        menuContent
                            .frame(maxWidth: 640)
                            .frame(maxWidth: .infinity)
                            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: onMenuHeight)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
        }
        .background(palette.elevated.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(form == .card ? "highlightPopoverCard" : "highlightPopoverSheet")
        .onChange(of: content.id) { _, _ in showsDetails = false }
    }

    private var editor: some View {
        ReadrNoteEditorSurface(
            title: content.isEmpty ? String(localized: "Add Note") : String(localized: "Edit Note"),
            quotedText: content.highlightedText, text: $noteDraft, theme: theme,
            editorID: "highlightPopoverNoteEditor", cancelID: "highlightPopoverEditCancel",
            saveID: "highlightPopoverEditSave", isSaving: isMutating, allowsEmptyText: true,
            errorMessage: mutationErrorMessage, errorID: "highlightPopoverMutationError",
            onSave: { onAction(.saveNote(noteDraft)) }, onCancel: { onAction(.cancelEdit) })
            .frame(width: form == .card ? 360 : nil, height: form == .card ? 340 : nil)
    }

    private var menuContent: some View {
        VStack(spacing: 8) {
            interactionContent.disabled(isMutating)
            if isMutating {
                ProgressView()
                    .accessibilityLabel("Updating highlight")
                    .accessibilityIdentifier("highlightPopoverMutationProgress")
            }
            if let mutationErrorMessage {
                Text(mutationErrorMessage)
                    .font(.footnote)
                    .foregroundStyle(palette.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .accessibilityIdentifier("highlightPopoverMutationError")
            }
        }
        .padding(.vertical, 12)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var interactionContent: some View {
        if mode == .confirmingDelete {
            VStack(spacing: 8) {
                HighlightPopoverExcerpt(content: content, theme: theme)
                HighlightPopoverDeleteConfirm(theme: theme, onAction: onAction)
            }
        } else {
            VStack(spacing: 8) {
                annotationMenu
                if showsDetails { details }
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
            additionalItems: overflowItems, drawsSurface: false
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
                    .font(.callout)
                    .foregroundStyle(palette.ink)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("highlightPopoverNotePreview")
            }
        }
    }
}
#endif
