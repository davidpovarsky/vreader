// Readr annotation create mode over VReader's existing selection/router
// contract. The captured text stays unchanged; preview and VReader-only
// Translate/Define actions remain reachable in the native overflow menu.
#if canImport(UIKit)
import SwiftUI

struct SelectionPopoverView: View {
    let selectionText: String
    let theme: ReaderThemeV2
    let onAction: (SelectionPopoverAction) -> Void
    let onClose: () -> Void
    var supportsPDFListenFromHere = false
    var showsAnnotationActions = true
    var onShare: (() -> Void)? = nil
    @State private var showsSelection = false
    private var palette: ReadrPalette { ReadrPalette(theme: theme) }
    private var hasText: Bool {
        !selectionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 8) {
            if showsSelection, hasText {
                Text(selectionText)
                    .readrSerif(14.5, relativeTo: .callout)
                    .foregroundStyle(palette.ink)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(palette.elevated, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityIdentifier("selectionPopoverPreview")
            }
            ReadrAnnotationMenu(
                mode: .create, theme: theme,
                colorIdentifierPrefix: "selectionPopoverColor-",
                noteIdentifier: "selectionPopoverNote", askIdentifier: "selectionPopoverAskAI",
                listenIdentifier: "selectionPopoverRead", copyIdentifier: "selectionPopoverCopy",
                moreIdentifier: "selectionPopoverMore", removeIdentifier: "selectionPopoverRemove",
                pressedColor: nil, onHighlight: { onAction(.highlight($0)) },
                onNote: { onAction(.note) }, onAsk: hasText ? { onAction(.askAI) } : nil,
                onListen: hasText ? { onAction(supportsPDFListenFromHere ? .readFromHere : .read) } : nil,
                onCopy: { onAction(.copy) }, onRemove: nil, additionalItems: overflowItems,
                showsAnnotationActions: showsAnnotationActions
            )
        }
        .frame(maxWidth: 640)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("selectionPopover")
    }

    private var shareItems: [ReadrAnnotationMenuItem] {
        guard hasText, let onShare else { return [] }
        return [.init(id: "selectionPopoverShare", title: "Share",
                      systemImage: "square.and.arrow.up", action: onShare)]
    }

    private var overflowItems: [ReadrAnnotationMenuItem] {
        SelectionPopoverActionRow.overflowActions.map { row in
            ReadrAnnotationMenuItem(id: row.accessibilityIdentifier, title: row.label,
                systemImage: row.systemImage, action: { onAction(row.dispatchAction) })
        } + (supportsPDFListenFromHere && hasText ? [
            .init(id: "selectionPopoverReadSelectedText", title: "Read selected text",
                  systemImage: "speaker.wave.2", action: { onAction(.read) })
        ] : []) + shareItems + [
            .init(id: "selectionPopoverShowText", title: showsSelection ? "Hide selected text" : "Selected text",
                systemImage: "text.quote", action: { showsSelection.toggle() }),
            .init(id: "selectionPopoverClose", title: "Close", systemImage: "xmark", action: onClose)
        ]
    }
}
#endif
